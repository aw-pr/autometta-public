# Stage card 447: The contract, the loop design and two skills say what the code does

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/447-owed-prose-truth-ups
- **Source:** Backlog after the 24 December cutover. Operator, 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens." The clone A wording was on the list put to the operator, who answered on 23 December 2026: "yes to the ten frozen blocks and 391 and approced all you list".
- **Proposal:** P-20261224-0b70; P-20261222-4ae5, the places in the two skills
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** docs/dispatch-contract.md, docs/tick-loop.md, skills/autometta-escalations/SKILL.md, skills/autometta-requeue/SKILL.md, scripts/owed-prose-truth-ups-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 makes about a dozen prose edits against a frozen test. Opus 5.6 reads each against the code it describes, from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Each of these was checked against the code at `f0ee1f6e`.

| Place | What it says or leaves out | What happens |
|---|---|---|
| `docs/dispatch-contract.md`, "Retiring a card", step 4 | Clearing a halt with a blown spend cap is the job of `autometta tick --reset-halt` | That form resets every enabled subscriber, and it keeps a halt while the token cap is exhausted. |
| The same, "Canonical `halt_reason` values" | An operator clears a halt with `autometta tick --reset-halt` (`--reset-tokens` for a token breach), and a requeue clears one | The same scope. `requeue-stage.sh --keep-budget` leaves the halt alone. |
| The same, "Drain mode", "Not a halt clearer" | `tick.sh --reset-halt` | The same scope, under a name an installed copy does not offer. |
| The same, "Separation of powers", the worker bullet | The frozen lines are read-only to the worker | The worker prompt opens an earlier card's block that the card amends by name. |
| The same, "Fixer after a verifier FAIL" | Every frozen block is outside the fixer's write authority | The fixer prompt opens a named amendment, for the listed assertions only. |
| The same, the card-test receipt | It records the card hash and base commit | It also keeps what each command printed, under `outputs`. A reader does not learn to look. |
| `skills/autometta-escalations/SKILL.md`, the recovery route | No word of `reassess --when-idle` | A chat with another stage running is not told that the verb can wait. |
| The same, Procedure step 2 | Names four facts of a stage escalation | It omits `Worker starts:` and `Fixer rounds used:`. |
| `skills/autometta-requeue/SKILL.md`, Procedure | The command to copy has no flag | It clears the repo's halt and failure count, against the skill's own recovery policy. |
| `docs/tick-loop.md`, "The effective period" | `max(plist_interval, fire_duration)` | launchd counts the interval from the end of a fire, so a short fire and the interval add (P-20261224-0b70; card 391 records the measurement). |

## Objective

A reader of these passages gets the same answer as the code, the prompts and the commands they describe.

## Inputs (read these in your own context)

- `scripts/owed-prose-truth-ups-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- The four documents under Deliverables, at the places named.
- `scripts/budget.sh`: `budget_reset_halt`. `scripts/tick.sh`: the `--reset-halt` option handling. `scripts/requeue-stage.sh`: the option loop and the block that clears the halt.
- `templates/worker-prompt.md` and `templates/fixer-prompt.md`: the frozen-block rule.
- `scripts/card-test.sh`: where `outputs` is filled and written.
- `docs/tick-loop.md`: the `reassess --when-idle` passage. `scripts/escalations.sh`: the fact labels.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `docs/dispatch-contract.md`, the three halt passages. Every reset command reads `autometta tick --reset-halt <repo-path>`, or its sentence says that it covers every enabled subscriber.
   - Retirement step 4: the manual lines leave any halt in place. Clearing it is a separate decision, and an exhausted token cap keeps it. The `sh` block stays byte for byte.
   - Canonical halt reasons: the per-repo form, which keeps the halt while the token cap is exhausted; the form with no path, which covers every enabled subscriber and alone takes `--reset-tokens`; and a requeue, which clears a halt unless `--keep-budget` is passed and refuses with exit 3 while a spend cap is exhausted.
   - "Not a halt clearer": the per-repo command in place of `tick.sh --reset-halt`.
2. The same file, the frozen-block rule. The worker bullet keeps its own card's block read-only and names the one exception: an earlier card's block that this card amends by name. The fixer paragraph keeps Git metadata, the card and its own frozen block outside its write authority, and opens an earlier card's block that this card amends by name, for only the assertions the amendment lists.
3. The same file, the sentence on the card-test receipt: it also keeps the end of what each command printed, under `outputs`.
4. `skills/autometta-escalations/SKILL.md`, "Choose a recovery route before spending an attempt": one short paragraph. When another stage may still be running, add `--when-idle` to `phat-controller reassess`. It needs the repair claim and `dispatch_before` at most 24 hours ahead, and until that deadline a busy repo starts no pending card.
5. The same file, Procedure step 2: name `Worker starts:` and `Fixer rounds used:` with the other facts, as facts that appear when there is something to report.
6. `skills/autometta-requeue/SKILL.md`, Procedure:
   - The first command passes `--keep-budget`. The plain form `requeue-stage.sh <repo-root> <stage-id>` stays in the section, spelled so (card 289's frozen test reads it), after a sentence that says that without `--keep-budget` it clears the repo's halt and consecutive failures.
   - The sentence that says the script clears the halt says which form does.
   - The `--discard` command passes `--keep-budget`.
   - "re-run the plain command" now means the same command again.
   - Flags stay before the two positional arguments: the script stops reading options at the first positional.
7. `docs/tick-loop.md`, "The effective period": launchd counts `StartInterval` from the end of a fire, so the period is about `fire_duration + plist_interval`, and a queued scan can start a fire sooner. Remove the two statements that follow from the old formula. The measurements stay.

## Constraints

- Prose only. No script, schema or template changes.
- No contract version bump: these are wording changes. "Contract version" and its table stay as they are.
- Change only the passages named. Retired-card commands and frozen blocks elsewhere stay.
- Name no key, token, reference or place where one is kept.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/owed-prose-truth-ups-contract-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh own_block_closed
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh period_keeps_measurements
- green: bash scripts/contract-version-seven-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/context-handover-contract-smoke.sh
- green: bash scripts/operator-guidance-contract-smoke.sh
- green: bash scripts/requeue-handoff-guidance-contract-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh guidance
- green: bash scripts/escalation-file-facts-contract-smoke.sh
- green: bash scripts/escalation-recovery-display-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh

## Acceptance criteria

Seat for every criterion: worker and verifier, from the checkout root, one command at a time.

1. **A halt reset is described at its real scope.** Check 1 exits 0. Cases `retire_halt`, `clear_halt` and `drain_halt`, one for each passage under Deliverable 1. Baseline: red.
2. **The frozen-block rule matches both prompts.** Cases `worker_amendment` and `fixer_amendment` pass (baseline: red), and `own_block_closed` passes before and after.
3. **The receipt's `outputs` is named.** Case `receipt_outputs`. Baseline: red.
4. **The escalations skill offers the waiting reassessment and names every fact (P-20261222-4ae5).** Cases `when_idle` and `episode_facts`. Baseline: red.
5. **The requeue skill's commands keep the budget state (P-20261222-4ae5).** Case `requeue_keeps_budget`. Baseline: red.
6. **The effective period is the sum (P-20261224-0b70).** Case `effective_period` (baseline: red), and `period_keeps_measurements` passes before and after.
7. **Nothing beside them is lost.** Every green Check exits 0.
8. **The new words are true.** The verifier quotes each changed sentence beside the line of `scripts/`, `templates/` or `docs/tick-loop.md` that it rests on. A sentence that carries the words the test looks for and says something false fails. The verifier confirms that the retirement step's `sh` block is unchanged.
9. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. It then reads `git diff <dispatch-base-sha> -- docs skills`, which compares the base with the working tree, and confirms that only the passages under Deliverables differ.

Criteria 8 and 9 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/owed-prose-truth-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:80ab45705ab5b3045536096624457ee3c61c3f60594b11cae3232fad15d36432`
- **Oracle proof:** At `f0ee1f6e`, Check 1 exits 1. First failure: `retire_halt: docs/dispatch-contract.md: resets every subscriber without saying so`. Nine more cases are red, each at the passage it names; `own_block_closed` and `period_keeps_measurements` are controls and pass. All twelve pass on a disposable stand-in. Thirty-two altered stand-ins, at least one for each rule, each turned its named case red. Author scratch, not committed: `standin.py`, `mut447.py`, `mut447.log`, `base447.log`.
- **Regression list:** On the stand-in, 59 existing smokes that name one of the four documents or scan the skills were run one at a time (`reg447.tsv`, `reg447b.tsv`, `reg447c.tsv`, author scratch, not committed); 58 exit 0. `superseded-status-smoke.sh` exits 1 with the same `FAIL` lines on the base: this host's `python3` has no `jsonschema`, and its one-definition case also fails. It reads the retirement procedure this card edits and is not a Check for that reason. `paused-tick-is-announced-contract-smoke.sh` was stopped once with its runner and then passed alone. Not run: `phat-controller-smoke.sh`, `pipeline-pair-smoke.sh` and `tick-profile-smoke.sh`, which name a document only as a fixture path or a comment. Strict lint's `neighbour-checks` notes list the Checks of earlier cards on these four documents. Those not listed under Checks are left out because this card changes prose only: the ones that read the prose were run as above, and the rest drive scripts this card does not touch.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 8 gives meaning to the verifier. Elsewhere the documents may still hold older statements that no one has reported.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `scripts/requeue-stage.sh`, whose refusal message prints the fleet-wide reset form.
- `scripts/verify-sdk.py`: its advisor error already names Fable 5.2, so there is nothing to change.
- Ending a fleet fire while a slow repo is still working, which card 450 takes up. If it changes the period, it revises the sentence this card writes.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE stage-cards/447-owed-prose-truth-ups.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Colours describe the base. Require exit 0 on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
