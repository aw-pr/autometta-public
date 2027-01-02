# Stage card 413: Card 354's panel test dispatches a stage that exists

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/413-panel-fixture-has-a-stage-record
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of that day: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return." The operator approved this card's named amendment to card 354's frozen panel fixture, as recommended, on 23 December 2026 at about 16:00Z: "yes to both on 431, and run 402 and 413 as recommended".
- **Proposal:** P-20261223-c0c0
- **Capabilities:** orchestration
- **Path claims:** scripts/verifier-host-access-contract-smoke.sh, stage-cards/354-verifier-host-access.md, scripts/panel-fixture-has-a-stage-record-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for two lines of a test fixture and one card note. Opus 5.6 independently checks that the fixture moved and no assertion did.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `04d76e06`; no blocking contradiction and nothing to fold in. It reproduced all three digests and noted that the `unqueued` case alone does not prove ordering before the record completes, which card 394's `unrecorded` case covers.

## Surfacing concern

`bash scripts/verifier-host-access-contract-smoke.sh` exits 1 at `5994a536` in its `panel` case: `spawn-verifier.sh started 0 agents, not 3`, after `panel: could not record verifier_pid`. It first showed on the merged tree of the 23 December cutover, because cards 354 and 394 were built in different clones.

The fixture's `state/state.yaml` holds `stages: []`, so the case sends a panel at a stage that does not exist. Before card 394 the record write changed nothing, `yq` still exited 0 and the panel ran unrecorded. Card 394 reads the record back and starts no panellist without it. That is its rule: "no panellist starts until the stage names the panel in `verifier_pid`".

The rule is right and the fixture is wrong. The tick only dispatches stages it holds. `docs/verifier-panel.md` already says that a panel whose stage record was never written gives no synthesis, and `autometta panel`, the read-only hand route, skips the record. Card 354's case is about the sandbox of the Codex panel member, not about stage records. The case is also the only frozen test of that row of card 354's reach table, and while it is red it tests nothing.

The approved choice has a cost. A hand-run `spawn-verifier.sh` with the panel on, which `docs/verifier-panel.md` describes under "How to enable it", stays refused for a stage that is not in `state.yaml`, while a single verifier is not. `autometta panel <stage-id>` needs no record but is only a partial substitute: it is read-only, prints its verdict instead of saving it, and judges the main checkout, not a run worktree. The alternative was to let a panel launch when no stage record exists. `scripts/spawn-verifier-panel.sh` would have had to tell a missing stage from a failed write, card 394's rule and its guide sentence would have changed, and a panel nobody recorded could write a verdict with no `verifier_pid` for the tick to stop.

## Objective

Card 354's panel case dispatches a stage that its state file holds, and passes for the reason it was written.

## Inputs (read these in your own context)

- `scripts/panel-fixture-has-a-stage-record-contract-smoke.sh` (frozen). Read it first.
- `scripts/verifier-host-access-contract-smoke.sh`: `case_panel`.
- `stage-cards/354-verifier-host-access.md`: `Contract test`.
- `scripts/spawn-verifier-panel.sh`: the end of `main`, to read only.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/verifier-host-access-contract-smoke.sh`: this card authorises one amendment to card 354's frozen block. In `case_panel`, directly after the line that begins `card = s.write("17-panel"`, insert these two lines exactly, each indented by four spaces:

```python
    # No panellist starts until the stage record names the panel.
    (s.repo / "state/state.yaml").write_text("current_stage: 17-panel\nstages:\n  - id: 17-panel\n    status: in_progress\n")
```

2. `stage-cards/354-verifier-host-access.md`: set the `Assertions digest` line to the new digest. At the end append `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and this text word for word:

```text
Card 413 (P-20261223-c0c0), which records the operator's approval. In `case_panel` the fixture now writes `17-panel` into its `state/state.yaml` before it calls `spawn-verifier.sh`. The case used to send a panel at a stage the state file did not hold. Card 394 landed beside this card and starts no panellist until the stage record names the panel, so the case found 0 agents, not 3. Nothing else in the block changes. The case still proves that a panel starts three agents and that its Codex member stays in `workspace-write` when the card has the host access lines.

Digest before: `sha256:eb40025ed74fce125671ffb21d91c920989faf04e12fd05d617d14e0ce860d85`. Digest after: `sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195`.
```

| Card 354's digest | Value |
| --- | --- |
| Before | `sha256:eb40025ed74fce125671ffb21d91c920989faf04e12fd05d617d14e0ce860d85` |
| After | `sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195` |

## Constraints

- Nothing else in card 354's frozen block changes, and nothing else on card 354.
- `scripts/spawn-verifier-panel.sh`, `scripts/spawn-verifier.sh` and card 394's test stay as they are.

## Checks

- red: bash scripts/panel-fixture-has-a-stage-record-contract-smoke.sh
- red: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/panel-fixture-has-a-stage-record-contract-smoke.sh records unqueued
- green: bash scripts/panel-cleanup-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The panel case works again (P-20261223-c0c0).** Check 1, `panel`: card 354's `panel` case passes, and still fails with `the grant reached the Codex panel member` when a copy of the panel script gives that member full access. Check 2 exits 0 with all fourteen cases run.
2. **The amendment is recorded.** Check 1, `owners`: card 354's block changed only as Deliverable 1 says, and its card carries the new digest and the note, word for word. `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/354-verifier-host-access.md --base <dispatch-base-sha>` exits 0.
3. **Records and rules stay.** Check 3, `records`: card 354's earlier text is unchanged. `unqueued`: a panel for a stage that is not in `state.yaml` exits 1, starts no agent and writes no verdict; `autometta panel` starts three agents for the same stage and changes no state; and the refused panel starts three once the stage is recorded. Checks 4 and 5 stay green.
4. **Scope.** The verifier reads the working tree: `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Only claimed paths changed. If a rebase moved `HEAD` past that base, files from the landed head are not this stage's. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/panel-fixture-has-a-stage-record-contract-smoke.sh`
- **Assertions digest:** `sha256:e8ce214f7ee07b2cd3b6384d39ba2908b1b23edecd76bf9428ea65f0c61f64d5`
- **Oracle proof:** At `5994a536`, Check 1 exits 1 on the host and in the Codex sandbox: `panel: card 354's panel case exits 1: started 0 agents, not 3; owners: card 354's smoke is not amended`. Run alone, card 354's other thirteen cases pass there. `records` and `unqueued` are controls and pass on the base. With Deliverables 1 and 2 applied from this card's own text to a disposable stand-in, all four cases and card 354's full smoke pass on the host and in the Codex sandbox, and the gate command in criterion 2 exits 0. Sixteen altered stand-ins each turned their named case red: two for `panel`, six for `owners`, two for `records`, six for `unqueued`. One of the six, a refusal that writes a verdict, was red only once the write came after the panel had ended (mutant 14: green in `mut413.log`, red in `mut413b.log`). Author scratch, not committed: `mut413.log`, `mut413b.log`, `stand-sandbox.log`, `base-sandbox.log`.
- **Residual risk:** `unqueued` does not catch a panel that starts without waiting for the record, because the refusal can stop it first (mutant 12, green in `mut413.log`), nor a verdict that the stopped panel deletes itself. For the first, card 394's `unrecorded` is the test, and it turned red on that change (`mut413c.log`). The smoke pins today's digest of card 354's block, so a later authorised amendment of that block turns `owners` red. `panel` finds the line that sets `PANEL_CODEX_SANDBOX` by its text and says so if it moves.
- **Preparation receipt:** Harness card. Seats checked, every pin of card 354's digest and every documented way to start a panel searched for, base red, stand-in green and mutants recorded. Checks 4 and 5, `panel-failure-criteria-contract-smoke.sh` and `panel-process-group-contract-smoke.sh` exit 0 on the base and on the stand-in. Usage recorded by the parent.

## Out of scope

Any change to when a panel may start, the wording of the refusal, a read-back for single verifiers, and `docs/verifier-panel.md`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for two fixture lines and one note. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or a test altered beyond Deliverable 1 fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3 with jsonschema and yaml. Homes and agents are disposable stand-ins. No network or live credentials. Run each Check in the foreground.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/panel-fixture-has-a-stage-record-contract-smoke.sh` these expectations move:

- `owners`: card 354's smoke and its declared digest are `sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195`; now `sha256:491aeabd4324474407e4fd98f831230ee0c31e5148794e864f7b56d0e118cec6`.
- `owners`: card 354 ends with this card's note; now the first Amendment is that note, word for word, and a second Amendment of 31 December 2026 names both digests.

The assertions digest moves from `sha256:cee93aa70f4326f086cc0f443a381a0975c3ab1a27119dd810c1e22123fb73fc` to `sha256:e8ce214f7ee07b2cd3b6384d39ba2908b1b23edecd76bf9428ea65f0c61f64d5`.
