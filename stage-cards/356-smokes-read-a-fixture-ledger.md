# Stage card 356: Hook and ledger smokes read a fixture ledger

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/356-smokes-read-a-fixture-ledger
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261220-c2fb
- **Also closes:** P-20261222-9ad8
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a small change to test scaffolding. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `a34f52c6`. No blocker. The unreadable-ledger case shows the tests work with reads denied, not that no open is attempted; the verifier's static reading of the change covers that.
- **Path claims:** scripts/lib/test-escalation-context.py, scripts/ledger-recurrence-event-contract-smoke.sh, scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh, scripts/smokes-read-a-fixture-ledger-contract-smoke.sh

## Surfacing concern

Four smokes depend on what the operator's proposals ledger holds, or on nobody writing to it.

- `scripts/lib/test-escalation-context.py` starts the real hook with an environment that names no ledger, so the hook reads `memory/proposals.jsonl` of the checkout. The hook shows three lessons a turn. Once the ledger held more than three for orchestration chats, the second turn delivered the rest and every test that expects silence there failed. At `c03c05d` this turns the headless-delivery case of `scripts/hermetic-smokes-contract-smoke.sh` red, all three tests of `scripts/bounded-hook-history-smoke.sh`, and 7 of 21 in `scripts/escalation-context-smoke.sh`. With `PROPOSALS_LEDGER_PATH=/dev/null` all 21 pass. The hook is right; the tests lack a fixture.
- `scripts/ledger-recurrence-event-contract-smoke.sh` and `scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh` checksum the checkout's ledger at the start and the end. Any chat that appends in between fails them.

P-20261222-9ad8 holds two other items, the node-missing skips and three uncovered tick guards. The operator approved only its fixture-ledger half, and the other two stay open.

## Objective

The four smokes give the same result whatever the checkout's `memory/proposals.jsonl` holds and whoever writes to it, and they do not open it.

## Inputs (read these in your own context)

- `scripts/smokes-read-a-fixture-ledger-contract-smoke.sh`, the frozen test.
- `scripts/lib/test-escalation-context.py`, `setUp` and `invoke`.
- `scripts/ledger-recurrence-event-contract-smoke.sh` and `scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh`: the lines before the BEGIN marker, and `live_ledger` inside the block.
- `scripts/hermetic-smokes-contract-smoke.sh`, the headless-delivery case, and `scripts/bounded-hook-history-smoke.sh`, `setUp`. Both load the shared test class.
- `scripts/proposals.sh`, the header comment and `guard_ledger_write`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/test-escalation-context.py`: `setUp` creates an empty ledger file inside the test's own temporary directory and names it in `PROPOSALS_LEDGER_PATH` in `self.env`, replacing any inherited value.
2. `scripts/ledger-recurrence-event-contract-smoke.sh` and `scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh`: scaffolding before the BEGIN marker makes the block's `root` a private copy of the tree under test. The copy is a git checkout with its own `memory/proposals.jsonl`, created there and not copied from the checkout. The block's own `live_ledger` then names that fixture. Remove the copy on every exit, pass or fail. The block sets its own EXIT trap, so clean up outside the shell that runs the block.

## Constraints

- Every frozen block stays byte for byte as it is, in these smokes and in `scripts/hermetic-smokes-contract-smoke.sh` and `scripts/bounded-hook-history-smoke.sh`.
- The `live_ledger_untouched` case keeps its meaning: a writer that appends to its own tree's ledger still fails there.
- No change to `scripts/hooks/`, `scripts/proposals.sh` or `memory/proposals.jsonl`.
- The copy carries the working files, including uncommitted changes, so the smokes judge the tree they are run from.
- Arguments pass through: `<smoke> <case-name>` still runs one case.

## Checks

- red: bash scripts/smokes-read-a-fixture-ledger-contract-smoke.sh
- red: bash scripts/hermetic-smokes-contract-smoke.sh headless-delivery
- red: bash scripts/bounded-hook-history-smoke.sh
- green: bash scripts/ledger-recurrence-event-contract-smoke.sh
- green: bash scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and each exits 0. The frozen test plants seven lessons in a private tree and requires the headless-delivery and hook-history smokes to pass there, both ledger smokes to pass while a neighbour appends, all four to pass with that ledger unreadable, and both ledger smokes to fail at `live_ledger_untouched` when the writer leaks into its own tree.
2. The verifier runs `bash scripts/escalation-context-smoke.sh` and it exits 0 with 21 tests run. It exits 1 with 7 failures at the base.
3. The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA and confirms that only Path claims changed, that no line inside any frozen block changed, and that each copy of the tree is removed on a passing and a failing exit.

## Contract test

- **Test file:** `scripts/smokes-read-a-fixture-ledger-contract-smoke.sh`
- **Assertions digest:** `sha256:2728a174cb7a9dec767d6ca45c5ecc423a2dc14990406decb701e8a68a2fd26e`
- **Oracle proof:** At `c03c05d` the test exits 1 at `headless_delivery: exit 1 with advice in the live ledger`. Run alone, `hook_history` fails on "Advice from the proposals ledger" where the test expects no output, `recurrence_neighbour` and `lookup_neighbour` fail at the inner `live_ledger_untouched`, `live_unread` fails with "Permission denied" on the planted ledger, and `recurrence_teeth` and `lookup_teeth` fail because the leak reached the planted live ledger. `plant_is_live` is a control and passes: it is the witness that the planted lessons are what a chat gets by default. A throwaway stand-in passed all eight cases in about 65 seconds. Mutants of it failed where they should: a checksum that always agrees (both teeth cases), a fixture copied from the live ledger (`live_unread`), advice never delivered (`plant_is_live`).
- **Residual risk:** The frozen test does not detect a temporary copy left behind, because `mktemp -d` on macOS ignores `TMPDIR`. Criterion 3 covers it. The contract gate, not this test, refuses an edit inside another card's frozen block.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, stand-in and mutants done; regression results are in Checks and criterion 2. The parent records the cold read and usage.

## Out of scope

- The node-missing skips and the uncovered tick guards in P-20261222-9ad8.
- Which lessons the hook delivers, and how many a turn.
- Other smokes that start the hook with their own ledger already set.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker and verifier pair. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status and output for each. Missing evidence fails. Put unrelated findings in `additional_findings`.

## Family-specific notes

Everything runs offline in temporary directories. No Check needs the process table: the hook tests supply their own `ps` or replace the ancestry probe. The claim on `scripts/lib/` makes the tick refuse to pair this card, so it runs alone.
