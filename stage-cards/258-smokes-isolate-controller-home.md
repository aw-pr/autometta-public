# Stage card 258: A smoke that builds its own controller home never reads another

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/258-smokes-isolate-controller-home
- **Proposal:** P-20261210-7bb7
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** low
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. Adding one export to eight test files is a mechanical sweep, so low worker effort and no frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 10 December 2026, pooled with cards 258 to 261; nothing material. Two minor points noted: the `static` case proves each file sets `AUTOMETTA_HOME`, and the diff shows it is set beside the deprecated name to the same directory.

## Surfacing concern

`autometta_controller_home` reads `AUTOMETTA_HOME` first and the deprecated `PHAT_CONTROLLER_HOME` second. Ten smokes build a temporary controller home and export only the deprecated name. Wherever `AUTOMETTA_HOME` is already exported, the code under test reads that other home instead of the fixture. `autometta card-test` exports it, so on 10 December `cap-resolution-smoke.sh` failed there at "effective cap is the host default (expected 40000000, got 20000000)" and had to be dropped from card 257's Checks. Seven of the ten fail this way; a regression check that fails for its environment is a check nobody can list on a card.

## Objective

Every smoke under `scripts/` and `tests/` that sets `PHAT_CONTROLLER_HOME` also sets `AUTOMETTA_HOME` to the same directory, and passes whatever `AUTOMETTA_HOME` the caller exported.

## Inputs (read these in your own context)

- `scripts/resolve-root.sh` (`autometta_controller_home`, the precedence)
- `scripts/readiness-headroom-contract-smoke.sh` (the pattern to copy: both names exported to one temporary directory)
- The eight files in Deliverables
- `scripts/smokes-isolate-controller-home-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. In each of these files, set `AUTOMETTA_HOME` to the same directory wherever `PHAT_CONTROLLER_HOME` is set:
   - `scripts/adjudicated-spend-smoke.sh`
   - `scripts/alerts-table-smoke.sh`
   - `scripts/cap-resolution-smoke.sh`
   - `scripts/fleet-ticker-smoke.sh`
   - `scripts/installed-build-warning-smoke.sh`
   - `scripts/live-share-smoke.sh`
   - `scripts/ticker-spend-smoke.sh`
   - `tests/drain-scope-smoke.sh`

## Constraints

Path claims: `scripts/adjudicated-spend-smoke.sh`, `scripts/alerts-table-smoke.sh`, `scripts/cap-resolution-smoke.sh`, `scripts/fleet-ticker-smoke.sh`, `scripts/installed-build-warning-smoke.sh`, `scripts/live-share-smoke.sh`, `scripts/ticker-spend-smoke.sh`, `tests/drain-scope-smoke.sh`.

- `scripts/fleet-ticker-smoke.sh` and `tests/drain-scope-smoke.sh` carry a frozen block. The export to change is outside the block in both (line 329 against block 454 to 459; line 22 against block 181 to 191). Do not edit inside a block: each file's digest must be unchanged, and `bash scripts/check-contract-test-gate.sh --worktree` must pass.
- `scripts/agent-activity-smoke.sh` and `scripts/agent-burn-smoke.sh` have the same defect inside their frozen blocks. Leave both untouched. The oracle exempts them by name, and re-freezing them is a separate decision.
- Change no assertion, fixture value or message in any smoke. The only change is the added variable.
- Do not edit `scripts/resolve-root.sh` or remove support for the deprecated name.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None is in this card's Deliverables.

## Checks

- red: bash scripts/smokes-isolate-controller-home-contract-smoke.sh
- red: bash scripts/cap-resolution-smoke.sh
- red: bash scripts/fleet-ticker-smoke.sh
- red: bash tests/drain-scope-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's two cases are the whole of its coverage.
   - `decoy_home`: with `AUTOMETTA_HOME` pointing at a decoy home whose `config.yaml` holds a value no smoke expects, each of the seven smokes that failed that way exits 0, and the decoy is byte-identical afterwards.
   - `static`: no smoke under `scripts/` or `tests/` sets `PHAT_CONTROLLER_HOME` without also setting `AUTOMETTA_HOME`, the two frozen exemptions aside.
2. The independent verifier confirms from the diff against the recorded dispatch base that only the eight claimed files changed, that every changed line adds or extends a home-variable assignment, and that `bash scripts/check-contract-test-gate.sh print` gives the same digest before and after for `scripts/fleet-ticker-smoke.sh` and `tests/drain-scope-smoke.sh`. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/smokes-isolate-controller-home-contract-smoke.sh`
- **Assertions digest:** `sha256:8ea8622495da435c95e92e2e937a43b2f6c84b6933736e1bc8e876a4f941ed09`
- **Oracle proof:** On dev `1e84430`, each case run alone fails: `decoy_home` at "scripts/adjudicated-spend-smoke.sh exited 1 under a foreign AUTOMETTA_HOME" and `static` at "PHAT_CONTROLLER_HOME set without AUTOMETTA_HOME in:" followed by the eight files. Each of the ten affected smokes was run with and without a foreign `AUTOMETTA_HOME`: nine fail with it and `ticker-spend-smoke.sh` passes both ways, so it is in `static` only. Positive control: in a scratch copy outside the repo with `AUTOMETTA_HOME` added beside each assignment in the eight files, both cases and the full run passed.

## Out of scope

Re-freezing `agent-activity-smoke.sh` and `agent-burn-smoke.sh`. Retiring `PHAT_CONTROLLER_HOME`. Changing what `card-test` exports.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories. The oracle's `decoy_home` case takes about 15 seconds.

The three smokes marked red beside the oracle are red on the base wherever `AUTOMETTA_HOME` is exported, which is how `autometta card-test` and a dispatched seat run them (recorded by card-test on `2d3a179`: cap-resolution at "expected 40000000, got 20000000", fleet-ticker at its column alignment cases, drain-scope at "start over nothing succeeds"). In a shell with the variable unset they pass on the base. After this stage they pass either way.
