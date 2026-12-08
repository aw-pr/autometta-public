# Stage card 250: Status shows live agents in a repo that is switched off

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/250-status-live-agents-when-off
- **Proposal:** P-20261207-d5cd
- **Capabilities:** observability
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol implements a small status change; Opus, in the other family, checks the rendering in both layouts.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 245, 250, 246 and 247 on 8 December 2026. One material finding (card 246: the oracle did not accept a harness path as a seeding seam) and five minor ones were folded into the cards and oracles before queueing.

## Surfacing concern

On 7 December `autometta status` showed emergence-viewer as `off` with stage `-` while its Codex verifier (pid 68396) was still running. A "no dispatch in flight" check before a Homebrew reinstall relied on that table and missed it. The operator approved P-20261207-d5cd on 8 December: "status lists in-flight agents for disabled repos".

## Objective

A disabled repo with a live registered agent reads as `in-flight` in the status column, and each live agent is listed under the repo's row. A disabled repo with no live agent prints exactly as it does today.

## Inputs (read these in your own context)

- `scripts/status.sh` (`print_repo`, `print_compact_repo`, `pid_state`)
- `scripts/register-agent.sh` (the registry record at `state/active-agents/<pid>.json`)
- `scripts/status-loop-smoke.sh` (card 107's frozen smoke; must stay green)
- `scripts/status-live-agents-when-off-contract-smoke.sh` (this card's frozen oracle)
- `MANUAL.md`, the `autometta status` row

## Deliverables

1. `scripts/status.sh`: for a subscriber with `enabled` not `true`, read `<repo>/state/active-agents/*.json`. A record whose `pid` passes `kill -0` is live. If any record is live, the repo's status column reads `in-flight` in the wide and the compact layout. Directly under the row, print one line per live agent, beginning with two spaces and `in flight:`, and naming the role, family, pid (as a separate word) and the stage (the `card_path` file name without `.md`). A record whose pid is not alive is not listed and does not change the row. With no live record, the row is unchanged (`off` followed by `-` in every other column).
2. `MANUAL.md`: the `autometta status` row says a disabled repo with a live registered agent reads `in-flight` and lists each agent on an `in flight:` line.

## Constraints

Path claims: `scripts/status.sh`, `MANUAL.md`.

- Enabled repos render exactly as today. Card 107's frozen smoke (`scripts/status-loop-smoke.sh`) stays green unchanged.
- Read-only: status never deletes, rewrites or prunes registry files, and never signals a process other than with `kill -0`.
- A malformed or unreadable registry file is skipped without failing the command or printing an error into the table.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None of them reads this card's claimed files.

## Checks

- red: bash scripts/status-live-agents-when-off-contract-smoke.sh
- green: bash scripts/status-loop-smoke.sh
- green: bash scripts/ticker-fit-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The green Checks after the frozen smoke are regressions that read the same files. The frozen oracle covers these cases, which are the whole of its coverage. An off repo with one live and one dead registration reads `off` and `in-flight` and has exactly one `in flight:` line, under its row, naming verifier, codex, the live pid and `72-viewer-thing`. The dead pid is not listed. An off repo with no registrations, and an off repo with only a dead registration, both print the unchanged `off - - - -` row. In the compact layout (60 columns) the live agent is listed and the status line reads `in-flight`.
2. The independent verifier reads the diff for the read-only and malformed-file constraints, checks that two live agents in one off repo give two `in flight:` lines (the oracle registers only one), and reads the `MANUAL.md` row. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/status-live-agents-when-off-contract-smoke.sh`
- **Assertions digest:** `sha256:83392e72e3b52b8ab53fd1a71b9a582bd5819caa69371bd64e88c69b0246e0fc`
- **Oracle proof:** On dev `6ed0994` (dev `542f6e5` plus card 245), `bash scripts/status-live-agents-when-off-contract-smoke.sh` exited 1 at "wide: off repo with a live agent reads as idle: offlive off - - - -". The real `status.sh` rendered the fixture's subscriber table, so the off branch was reached. A live `sleep` child and a reaped `bash` pid provide the live and dead registrations. Positive control: a 12-line scratch patch to the off branch of `status.sh` passed the oracle with `status-loop-smoke.sh` still green, and was then reverted. Baseline note: `scripts/superseded-status-smoke.sh` is red on the base only because the `jsonschema` Python module is missing on this machine. That is an environment gap unchanged from the base, so it is not a Check. Re-frozen before queueing after the cold read (previous digest `sha256:d7d4bd9b620c14de24f6fc780d1d4a6957e0f6bae2345c34d44ec224b0b30b49`); the base red is unchanged.

## Out of scope

Listing agents for enabled repos with no current stage, `agent-ticker`, `fleet-watch`, the dashboard, pruning stale registry files, and `check-installed-build`.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle starts a `sleep` child it owns and checks it with `kill -0`, which works under workspace-write. It uses a stub `launchctl` and an isolated `AUTOMETTA_HOME`.
