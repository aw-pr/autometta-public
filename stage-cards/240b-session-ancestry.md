# Stage card 240b: Handle malformed process ancestry in wake-up checks

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/240b-session-ancestry
- **Proposal:** P-20261206-2edb
- **Depends on:** 240a-offline-smoke-homes
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Amendment authority:** park
- **Pairing rationale:** Stage 224 subscription seats. GPT-6.2 Sol implements the bounded harness change and Claude Opus 5.5 judges the frozen behaviour independently.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria.

## Surfacing concern

`ps` exposes display text that can contain unbalanced quotes. `shlex.split` raises before ancestry traversal reaches subsequent processes. The native waiter test also queries ambient ancestry when it owns its expected interactive payload.

## Objective

Never raise on, or stop traversal at, an ancestry entry whose command text cannot be parsed. An unparseable entry whose text still shows a Claude print (`-p` or `--print`) or Codex `exec` command counts as headless and suppresses delivery. Any other unparseable entry is passed over. Preserve classification and control-socket ownership for parseable entries. Give the native waiter test its own interactive ancestry.

## Inputs

- `scripts/lib/session_context.py`
- `scripts/lib/test_wakeups.py`
- `scripts/wakeups-smoke.sh`
- `scripts/session-ancestry-contract-smoke.sh`

## Deliverables

1. `scripts/lib/session_context.py`: Handle malformed command text in both headless detection and owning-server lookup, continuing traversal. Keep existing classification and socket selection rules for parseable entries.
2. `scripts/lib/test_wakeups.py`: Supply deterministic interactive ancestry in the native waiter subprocess and remove dependence on the test runner's process ancestry.

## Constraints

Keep hook delivery, wake quotas, socket ownership rules and all historical frozen checks. Use mocked ancestry and no real provider calls. British English prose. The orchestrator supplies the frozen smoke on the dispatch base.

## Checks

- red: bash scripts/session-ancestry-contract-smoke.sh

## Acceptance criteria

1. Both seats run the frozen smoke. It requires a malformed but recognisable headless command to suppress delivery and a malformed interactive command to remain interactive. It exercises the production interactive classifier with quoted text, a malformed entry, and valid Codex exec and Claude print ancestors beyond that entry. It also checks Codex socket discovery beyond a malformed entry using a stub local socket query. The native waiter test must pass without reading the hostile ambient process table. Run `bash scripts/wakeups-smoke.sh` as a regression. The verifier checks scope and independently reviews that ordinary quote parsing and socket ambiguity handling remain intact. Record other findings as follow-ups.

## Contract test

- **Test file:** `scripts/session-ancestry-contract-smoke.sh`
- **Assertions digest:** `sha256:5e9bb8b918d8c4db8084db5cbdcf135dda74fceeab0f3a91836f8a7ed82352d7`
- **Oracle proof:** On `0f65cfe`, the quoted interactive case succeeds, then `unparseable unrelated command: No closing quotation` causes exit 1.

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

PROPOSED-AMENDMENT

Criterion: Objective, first sentence. The verdict's criterion 2 judges it against the Constraint to keep hook delivery.
Reads now: Skip unparseable ancestry entries while preserving classification and control-socket ownership for parseable entries.
Proposed reading: Never raise on, or stop traversal at, an ancestry entry whose command text cannot be parsed. An unparseable entry whose text still shows a Claude print (`-p` or `--print`) or Codex `exec` command counts as headless and suppresses delivery. Any other unparseable entry is passed over. Preserve classification and control-socket ownership for parseable entries.
Reason: The Objective tells the worker to skip unparseable ancestry entries. The Constraints tell it to keep hook delivery, and docs/tick-loop.md states that rule: headless `claude -p` / `codex exec` ancestry suppresses delivery. The two sentences conflict when the unparseable entry is the dispatch's own. scripts/spawn-worker.sh and scripts/spawn-verifier.sh pass the whole prompt as an argument, ps prints it unquoted, and a single apostrophe makes the entry unparseable. The candidate follows the Objective, so it classifies such a dispatch as an interactive primary chat. The frozen smoke accepts this, because its malformed entry is always an unrelated process. The verifier's finding is correct and its class is correct: the fault is in the card. Deciding which sentence governs changes the meaning of the Objective, and this card's amendment authority is park, so the reading is proposed for the operator and nothing is applied.
Ruling: state/uat/240b-session-ancestry/referee/1/ruling.json

## Recovery log

7 December 2026, attempt 2. Operator approved the parked referee amendment above: "okay approve, lets action that." The Objective and frozen test now cover malformed headless commands. The previous digest was sha256:0b3e936ca4f9dec185fa703246b78b2549a0ce8ddcffe5086f9259fe4e5b9991. Restore only the two worker deliverables from the preserved attempt 1 commit ff8bc7d, reproduce the newly frozen failure there, and repair the classification. Retain its passing socket and waiter behaviour. Run the frozen smoke and the wakeups regression. Independent verification includes the revised objective and the existing constraints.
