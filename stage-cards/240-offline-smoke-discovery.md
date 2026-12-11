# Stage card 240: Run shell smokes regardless of executable mode

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/240-offline-smoke-discovery
- **Proposal:** P-20261206-dcd9, P-20261206-148e, P-20261203-c39f, P-20261206-c1a1
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Stage 224 subscription seats. GPT-6.2 Sol implements the bounded harness change and Claude Opus 5.5 judges the frozen behaviour independently.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria.

## Surfacing concern

The controller silently skips collected shell smokes at mode 0644. This dev head already tracks the previously missing executable bits. The synthetic mode-0644 input reproduces the discovery defect independently of file history.

## Objective

Run both executable and non-executable shell smokes through the existing offline suite, preserving the executable invocation, metered SDK exclusion, exit aggregation, controller isolation and shared Git config guard.

## Inputs

- `scripts/phat-controller.sh`
- `scripts/hermetic-smokes-contract-smoke.sh`
- `scripts/fixer-role-follow-ups-contract-smoke.sh`
- `scripts/verdict-class-contract-smoke.sh`
- `scripts/red-smokes-green-contract-smoke.sh`
- `stage-cards/198-verdict-failure-class.md`
- `stage-cards/210-red-smokes-green.md`
- `stage-cards/218-fixer-role-follow-ups.md`
- `scripts/offline-smoke-discovery-contract-smoke.sh`

## Deliverables

1. `scripts/phat-controller.sh`: Run mode-0644 regular shell smokes via Bash in the existing per-smoke subshell. Preserve direct execution for executable smokes, exclude sdk-cache-smoke.sh before either invocation, and keep ordinary failure aggregation and the shared config guard.

## Constraints

Historical amendments belong to the orchestrator. The worker leaves all historical assertions, mode bits, product policy and schema unchanged. No live SDK calls or live state changes. British English prose. The orchestrator supplies the frozen smoke on the dispatch base.

## Checks

- red: bash scripts/offline-smoke-discovery-contract-smoke.sh

## Acceptance criteria

1. Both seats run the frozen smoke. It uses the production suite runner to check exactly one invocation at each mode, shared fixture homes, zero live SDK calls and failure propagation for mode 0644. The existing guard probes, both historical fixer cases, the freeze gate from a clean checkout, and the verdict smoke with both live artefact locations poisoned must pass. The verifier checks the three source-card amendment records against the preparation diff and confirms the worker diff is confined to the controller. Record other findings as follow-ups.

## Contract test

- **Test file:** `scripts/offline-smoke-discovery-contract-smoke.sh`
- **Assertions digest:** `sha256:1315e1599465d413e7797571793f16c44cb8ef92935d7cae118613a14aaa1bd2`
- **Oracle proof:** On pristine `0f65cfe` the executable fixture ran and the SDK fixture was excluded. Exit 1 at mode 644: `mode 644 smoke did not run exactly once, or live smoke ran`. The three historical amendments are part of the preparation base. Their source cards record both digests and the scope of each change.

## Out of scope

Live subscriber state, publication, billing routes and cap changes.

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Preparation checkpoint 430k tokens. Ten total worker attempts including the initial attempt, subject to existing caps and recovery policy.

## Dispatch envelope

Record the check results, scope and frozen digest. The independent verifier owns PASS.

## Family-specific notes

Use the offline fixtures from the batch worktree. Claude verifies outside the Codex worker sandbox.
