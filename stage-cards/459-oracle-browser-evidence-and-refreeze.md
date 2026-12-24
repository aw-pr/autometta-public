# Stage card 459: Browser evidence, export probes and moved cases are settled before an oracle is frozen

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/459-oracle-browser-evidence-and-refreeze
- **Source:** Backlog after the 24 December cutover. Carded on the operator's words of 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261224-6d9d
- **Also closes:** P-20261224-8866, P-20261224-b208, P-20261224-131c, P-20261208-b19d
- **Capabilities:** orchestration, browser-evidence
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** skills/autometta-oracle/SKILL.md, scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 adds five short passages to one skill against a frozen test. Opus 5.6 reads them for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, read-only at `e02c09c3`, in `coldread/c459-460.md` of the batch 447 lanes directory. No blocker. Folded: the frozen case finds `--hide-scrollbars` without establishing that it is removed, so criterion 7 now names that probe. Not folded: the stand-ins and mutant outputs are author scratch, not committed, and the subscriber evidence behind the proposals lives outside this repo; neither changes what the card requires.

## Surfacing concern

Each of these cost an attempt or coverage, and each is something the oracle's author could have settled before freezing. At `f0ee1f6e` the skill has none of the five rules.

- **P-20261224-6d9d.** Promo-flow stage 126 shifted 4px on hydration. Default headless Chromium hides the scrollbar, so the tests passed. It took a repair and another verification.
- **P-20261224-8866.** Twelve passing phone cases timed out only under command-line tracing, and a library context trace worked. On stage 128 the worker then ran out of time on corrupt trace archives that appeared under one Node version and not under another.
- **P-20261224-b208.** A frozen check probed a future export with `Reflect.get`. Once the function existed TypeScript reported TS2774, and production code gained an optional signature it did not need.
- **P-20261224-131c.** A texture gained a black rim in WebKit while the measured boxes and 114 tests passed. It cost a fixer and a second verification.
- **P-20261208-b19d.** Cat-herdr amended contracts 27 to 29 without a map of the moved cases. Coverage dropped and had to be forwarded to another author mid-run.

## Objective

An author who follows the oracle skill would have met each of these five faults before the test was frozen.

## Inputs (read these in your own context)

- `scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-oracle/SKILL.md`: Procedure step 4, "Browser cases" and "Superseding frozen assertions".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The wording is the worker's, one to three sentences a rule. The test wants each rule whole within one list item or paragraph.

| # | Place in `skills/autometta-oracle/SKILL.md` | Rule | Case |
|---|---|---|---|
| 1 | "Browser cases" | A responsive hydration case compares horizontal position and width before and after hydration, with and without a space-taking scrollbar (Chromium's `--hide-scrollbars` default argument removed), at each breakpoint and its neighbours, recording `innerWidth` and `clientWidth` in each engine. | `scrollbars_around_hydration` |
| 2 | "Browser cases" | Before a card requires trace capture from specs with custom browser contexts or fixtures, the author rehearses it in trace mode on the runtime the seat uses, opens the artefact and records the working version on the card. Where command-line tracing fails while assertions pass, a library context trace is checked to capture the same actions. | `trace_capture_rehearsed` |
| 3 | "Browser cases" | Clipped or cropped imagery, fallback images included, gets an automated probe of edge pixels at several angles on screenshots in both engines, compared with a known-good renderer in each, with a control whose unsupported crop fails. | `clipped_edges_probed` |
| 4 | Procedure step 4, in its list | A frozen TypeScript test that probes an export not yet written is type-checked before freezing with the export absent and with a tiny directly callable stand-in. The uncertainty stays in the test's lookup, so production code needs no workaround. | `export_probe_compiles_both_ways` |
| 5 | "Superseding frozen assertions" | A batch that re-freezes earlier contracts writes the moved-case map (removed from one test, re-frozen in another) before dispatching oracle authors, and gives it to both the amending and the receiving authors. | `moved_case_map` |

## Constraints

- Guidance only. No script, schema, lint or gate changes, and no promise of one.
- Every existing line of the skill stays. The new passages are additions.
- Name no subscriber repo, stage number or host path in the added text.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh
- green: bash scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh neighbours_kept
- green: bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh
- green: bash scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh
- green: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/regression-rehearsal-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills

## Acceptance criteria

Seat for every criterion: worker and verifier, from the checkout root, one command at a time. Criteria 1 to 5 are judged by Check 1, which exits 0, in the case named. Baseline: each of those cases is red.

1. **Scrollbars around hydration (P-20261224-6d9d).** `scrollbars_around_hydration`.
2. **Trace capture is rehearsed (P-20261224-8866).** `trace_capture_rehearsed`.
3. **Clipped edges are probed (P-20261224-131c).** `clipped_edges_probed`.
4. **An export probe compiles both ways (P-20261224-b208).** `export_probe_compiles_both_ways`.
5. **Moved cases are mapped first (P-20261208-b19d).** `moved_case_map`.
6. **Nothing beside them is lost.** Every other Check exits 0. `neighbours_kept` passes before and after.
7. **They say what the table says.** The verifier quotes each added passage beside its row. A passage that carries the words and says something else fails, as does one that contradicts "Keep proof proportional". Named probe: the row 1 passage must say that Chromium's `--hide-scrollbars` default is removed or ignored; one that says to pass or keep it fails.
8. **Scope and prose.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. In the skill the diff adds lines and removes none, and the added text keeps the prose and naming constraints.

Criteria 7 and 8 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh`
- **Assertions digest:** `sha256:d58060e99114891eae28e9351d21d410c4043b477dc4edb05f3488fba034370b`
- **Oracle proof:** At `f0ee1f6e`, Check 1 exits 1. First failure: `scrollbars_around_hydration: Browser cases: no single list item or paragraph carries the rule`. The four other cases under criteria 2 to 5 fail too, each at its own missing rule. `neighbours_kept` is a control and passes on the base. Positive control: all six pass on two uncommitted stand-ins with different wording. Forty mutants of the first each turned red exactly the case they should: each rule dropped, commented out, moved to another section or with one element reversed or removed, and three control sentences removed. Author scratch, not committed: `si459.py`, `alt459.py`, `mut459.py`.
- **Regression list:** The existing smokes that read the oracle skill or scan the skills tree exit 0 on the base and on the first stand-in. The Checks are those that read the skill. `card-review-claims-scope-and-replay`, `card-review-interview-guidance`, `card-time-check-updates`, `session-start-escalations`, `vendor-staleness`, `tick-headroom`, `ledger-recurrence-event` and `lesson-lookup-and-ledger-guard` were rehearsed and are left out: they read a passage or file this card does not change. Other frozen smokes were not run and no full-suite baseline is given here; `scripts/merged-checks.sh` ran 274 Checks on this tree on 24 December with none red.
- **Neighbour note:** Strict lint also lists neighbours through cards 414, 398 and 377. `card-lint-checks`, `card-template-fields`, `card-template`, `escalations-and-yolo-guidance`, `fixer-collection-refusal-reason`, `fixer-dispute-evidence`, `prep-meter-passive`, `prompt-scratch-and-scope`, `readiness-headroom`, `routine-share-shows`, `run-design-batch-preparation`, `run-design-modes`, `yolo-park-card-defect` and `yolo-start-checks` are left out and were not run: none of them names `autometta-oracle`, and those cards claimed them for other files.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 7 gives meaning to the verifier.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, controls, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `skills/autometta-card-review/SKILL.md` and `skills/autometta-run-design/SKILL.md`.
- `templates/`, and any change to how card-test or the gate behaves.
- Changes in any subscriber repo.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing, similar size). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/459-oracle-browser-evidence-and-refreeze.md` and repeat the same call while it exits 3, with FILE outside the deliverables. Colours describe the base; require exit 0 on the candidate. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table, a browser or a TypeScript toolchain.
