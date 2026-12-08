# Stage card 248: A card can declare known worker-seat gaps

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/248-declared-seat-gaps
- **Proposal:** P-20261207-e6f1
- **Capabilities:** orchestration
- **Depends on:** 247-preparation-trial
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol implements a bounded harness change across lint, card-test and add-stage; Opus, in the other family, checks the grammar and the receipt path.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 248, 253 and 254 on 8 December 2026. Two material findings (253: a release could be undone by the next prompt; 254: what `--version` reports depends on root resolution) were folded into the cards before queueing.

## Surfacing concern

Cat-herdr cards 42 to 45 each carry two documented Codex-seat environment gaps: no tmux socket, and no PyPI access. Card-test's sandbox replay fails both green checks on every card while the host replay passes. So `add-stage` warned "no fresh passing receipt" on all four, despite fresh receipts. A warning that fires on every card trains the operator to ignore it. The operator approved P-20261207-e6f1 on 8 December: "a card may declare known worker-seat gaps; card-test records GAP, add-stage warns only on undeclared FAIL".

## Objective

A card lists its known worker-seat gaps under Metadata, one per Checks row, with the cause. `card-test` records a declared row's sandbox mismatch as GAP with the cause. `add-stage` treats GAP like WARN and still warns on any FAIL.

### Grammar

| Element | Rule |
|---|---|
| Line | `- **Seat gap:** check N: CAUSE`, in the `## Metadata` section only. Repeatable, one line per gap. Elsewhere on the card the text is not a declaration. |
| `check` | The literal word `check`, then N. A line without it is a `seat-gap` ERROR. |
| N | A positive decimal integer naming an existing row of `## Checks`, counted from 1 in card order (the same N as `check-N` and `sandbox-check-N` in the receipt). Zero, a word, or a number beyond the last row is a `seat-gap` ERROR. |
| `:` then CAUSE | CAUSE is the rest of the line after the first `:` following N, trimmed. Empty or blank is a `seat-gap` ERROR. |
| Whitespace | Runs of spaces around `check`, N and the colon are ignored. |
| Duplicate N | Two lines naming the same N is one `seat-gap` ERROR. |
| Scope | A gap covers only the worker-seat replay `sandbox-check-N`. It never covers the host replay `check-N`, the frozen test, lint, the contract gate or inputs. |

## Inputs (read these in your own context)

- `scripts/card-test.sh` (`replay`, `run_checks`, the receipt), `scripts/card-lint.sh` (`lint_card`, `metadata_value`, the `--json` plan), `scripts/add-stage.sh` (`fresh_card_test`)
- `templates/stage-card.md`, `skills/autometta-card-review/SKILL.md` ("4. Lint, then queue"), `MANUAL.md` (the `autometta card-test` row)
- `scripts/card-test-replay-contract-smoke.sh`, `scripts/card-test-dependency-baselines-contract-smoke.sh` (frozen; must stay green)
- `scripts/declared-seat-gaps-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/card-lint.sh`: parse Seat gap lines from Metadata by the grammar table. Report each violation as one finding with check name `seat-gap` (an ERROR under `--strict`), and add the declared gaps to the `--json` plan as a list of `{check, cause}` objects. Its JSON key is `seat_gaps`, an empty list when none is declared.
2. `scripts/card-test.sh`: when a `sandbox-check-N` replay does not match its expected colour and N is a declared gap, record status `GAP`. The reason keeps the existing text and adds the declared cause. A declared row that matches records PASS as before. Nothing else changes: the exit status is non-zero only for FAIL.
3. `scripts/add-stage.sh` (`fresh_card_test`): a receipt whose rows are PASS, WARN or GAP is fresh and passing. Any FAIL still produces `WARN card-test: <stage> has no fresh passing receipt`.
4. `templates/stage-card.md`: document the optional Seat gap line under Metadata, its form, that it covers only the worker-seat replay, and that card-test then records GAP.
5. `skills/autometta-card-review/SKILL.md` ("4. Lint, then queue") and the `autometta card-test` row in `MANUAL.md`: one sentence each. Declare a known worker-seat gap with its cause rather than accepting a warning on every card. A declared gap is not evidence that the check passes.

## Constraints

Path claims: `scripts/card-lint.sh`, `scripts/card-test.sh`, `scripts/add-stage.sh`, `templates/stage-card.md`, `skills/autometta-card-review/SKILL.md`, `MANUAL.md`.

- Frozen smokes `card-test-replay-contract-smoke.sh`, `card-test-dependency-baselines-contract-smoke.sh`, `card-test-contract-smoke.sh` and `card-lint-smoke.sh` stay green unchanged.
- A card with no Seat gap line behaves exactly as today in lint, card-test and add-stage.
- GAP never reaches the tick or a verifier verdict. It is a card-time receipt status only.
- Edit card-review only in "4. Lint, then queue". Cards 245 to 247 edit other sections first. The preparation trial (card 247) adds no new card-time check, and this is a relief from a warning, not a check.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `card-check-contract-smoke.sh` and `shared-preflight-contract-smoke.sh` exercise `card-lint.sh`, and `ready-siblings-contract-smoke.sh` exercises `add-stage.sh`. Their first failures must not change.

## Checks

- red: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- red/green after 247-preparation-trial: bash scripts/preparation-trial-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's seven cases are the whole of its coverage. They run the real `card-lint.sh`, `card-test.sh` and `add-stage.sh` against a disposable subscriber, with a Codex seat stand-in that sets `SEAT=sandbox`. `declared_gap`: lint accepts the line, the host row passes, the declared sandbox row is GAP carrying the cause, card-test exits 0, and add-stage prints no card-test WARN. `undeclared_fail`: the same failure without a declaration is FAIL, card-test exits non-zero and add-stage warns. `gap_passes`: a declared row that passes is PASS, and add-stage prints no card-test WARN for the all-passing receipt (this also witnesses the quiet add-stage branch on the base). `host_not_covered`: a declared gap does not excuse a failing host row, and add-stage warns. `two_gaps`: two declarations both record GAP with their own causes. `lint_grammar`: one good row with extra spaces lints clean. Out-of-range, zero, word, no cause, blank cause, missing `check`, and duplicate rows each trip exactly one ERROR, which is `seat-gap`. `template`: the template documents the line and GAP.
2. The green Checks are regressions for the replay, lint and card-test entry points. The qualified row guards card 247 once it lands.
3. The independent verifier reads deliverable 5 and the diff for the GAP-scope constraint (no tick or verdict consumer). These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/declared-seat-gaps-contract-smoke.sh`
- **Assertions digest:** `sha256:12e3a16d1a02b983af2ebb2b590e00a9e00b64efeaec29b3bcd867aa3d4f6144`
- **Oracle proof:** On dev `999c687` (cards 245, 250, 246 and 247 prepared, none landed), each case run alone:
  - `declared_gap` exits 1 at "declared gap not recorded as GAP", reason "expected green, exit 1: card-test-started-...". The stand-in seat's start marker shows the sandbox replay ran, and the host row passed.
  - `two_gaps` exits 1 at "two declared gaps not both GAP".
  - `lint_grammar` exits 1 at "lint range: want exactly one seat-gap ERROR", because lint said OK.
  - `template` exits 1 at "template does not document the Seat gap line".
  - `undeclared_fail`, `gap_passes` and `host_not_covered` pass on the base, as the regression guards should. They reach `add-stage.sh`, which accepted the fixture card and printed its WARN. That witnesses the add-stage path that `declared_gap` cannot reach on the base.

  No positive control was built; base red, those witnesses and assertion review are the proof.

## Out of scope

Declaring gaps for the host replay or the frozen test, changing the tick, verifier prompts or verdicts, and deciding which environment gaps exist on any machine.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle builds a disposable Git subscriber under a temporary directory, sets an isolated home and switches off live quota reads. It replaces the Codex seat with a local stand-in, so it needs no real sandbox.
