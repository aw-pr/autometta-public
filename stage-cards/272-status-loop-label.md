# Stage card 272: Status reliably reports a loaded fleet tick

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/272-status-loop-label
- **Proposal:** P-20261211-db67
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Same cross-family pairing as card 268 for a local shell change.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Added a long listing that exits unsuccessfully after the match. Named the fixture tools and preferred drain behaviour.

## Surfacing concern

Under `pipefail`, `grep -Fq` can exit as soon as it sees the fleet label, leaving `launchctl list` to die with SIGPIPE while writing the rest of the listing. The pipeline then reports 141 and status prints `NOT LOADED`. P-20261211-db67 records two such results in five live runs on 11 December.

## Objective

Report the fleet tick as loaded when a successful launchctl listing contains its label, even with substantial output after the match.

## Inputs (read these in your own context)

- `scripts/status.sh`, especially `print_loop_status`
- `memory/proposals.jsonl`, proposal P-20261211-db67
- `scripts/status-loop-label-contract-smoke.sh`, frozen oracle

## Deliverables

1. Fix the label probe in `scripts/status.sh` so a match cannot cut off the listing producer and turn success into a false negative.

## Constraints

Prefer draining the listing with fixed-string grep and redirecting its output. Keep the existing literal label search and the output for an absent label, failed listing or unavailable launchctl. Keep strict shell options, log age and warning handling, and subscriber output. Use only the offline fixtures for verification.

## Checks

- red: bash scripts/status-loop-label-contract-smoke.sh
- green: bash -n scripts/status.sh
- green: bash scripts/status-loop-smoke.sh
- green: bash scripts/status-live-agents-when-off-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. With no controller log, a short successful listing and a long successful listing with rows before and over 2 MiB after the match both show exactly `loop: loaded (com.autometta.tick.fleet, last fire unknown)`. A successful listing with the label absent and both short and long failed listings that emitted the label both show exactly `loop: NOT LOADED -- run: autometta install-launchagent`. A PATH without launchctl shows exactly `loop: unknown (launchctl unavailable)`. Each status invocation exits 0 with empty stderr.
2. The independent verifier checks the diff against the dispatch base. The implementation change is confined to the label probe in `scripts/status.sh`. The verifier confirms the probe preserves the producer's failure status and the Constraints, including the existing age and warning logic.

## Contract test

- **Test file:** `scripts/status-loop-label-contract-smoke.sh`
- **Assertions digest:** `sha256:d018a3b51075d5e1221530d34aea01f793377e2e434c6285636f7ec3cec6b535`
- **Oracle proof:** On `765f92e0`, the short, absent, failed and unavailable controls pass through production `status.sh`. The long fixture emits its final row to a draining reader and yields 141 with an early reader under pipefail. The full smoke then exits 1 at the long production assertion, which expects `loaded` and receives `NOT LOADED`.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

LaunchAgent installation, launchd or tick changes, and label matching policy.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per combined worker and verifier attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and implementation diff scope.

## Family-specific notes

The smoke invokes production `status.sh` with a restricted PATH containing only bash, dirname, grep and python3, inert jq and yq stubs, plus the launchctl fixture when available in an isolated environment with a temporary HOME, controller and PATH. The absent and unavailable cases use different fixtures. Neither seat needs launchd or network access.
