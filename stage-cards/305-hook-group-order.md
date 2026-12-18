# Stage card 305: Accept unrelated hook groups after Autometta hooks

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/305-hook-group-order
- **Proposal:** P-20261211-ef02
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus changes the settings comparison. Sol independently checks both families and stale controls. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only reviewA, no execution. Clarified marker ownership and install semantics. Added mixed groups, order, attributes, backups and waiter regressions.
- **Path claims:** scripts/lib/install-escalation-hook.py

## Surfacing concern

Cat Herdr can append a hook group after installation. The installer reconstructs the settings with its own groups last, so an otherwise healthy configuration triggers the host warning. A command-only presence check would miss restricted matchers and duplicate deliveries.

## Objective

Make the read-only hook check insensitive to where unrelated groups appear within each event.

## Inputs (read these in your own context)

- `scripts/lib/install-escalation-hook.py`, expected settings, marker ownership and the check branch.
- `scripts/install-escalation-hook.sh` and `scripts/init-host.sh`, single and combined checks.
- `scripts/lib/test_wakeups.py` and `scripts/lib/test-escalation-context.py`, waiter and migration regressions.

## Deliverables

1. `scripts/lib/install-escalation-hook.py` compares the complete managed groups per event for checks, ignoring intervening unrelated groups.

## Constraints

Preserve managed order, group boundaries, multiplicity, matcher and hook attributes. Treat a whole group as managed when any command contains either existing marker, including a third-party command containing that substring. A mixed managed and unrelated group is stale. Ignore only wholly unrelated groups. Retain the family definitions and expected_settings interface. Only check mode ignores placement. Explicit installation still backs up the original and moves managed groups after unrelated ones. Keep installation, migration, backups, status text and combined failure semantics. Use only disposable settings and offline fixtures.

## Checks

- red: bash scripts/hook-group-order-contract-smoke.sh claude
- red: bash scripts/hook-group-order-contract-smoke.sh codex
- red: bash scripts/hook-group-order-contract-smoke.sh all
- green: bash scripts/hook-group-order-contract-smoke.sh guards
- green: PYTHONDONTWRITEBYTECODE=1 python3 scripts/lib/test-escalation-context.py EscalationContextTests.test_codex_installer_migrates_preserves_and_checks
- green: bash scripts/hook-group-order-contract-smoke.sh install
- green: bash scripts/hook-group-order-contract-smoke.sh regressions

## Acceptance criteria

1. Both seats run Checks 1 to 3. Fresh settings and settings with unrelated groups appended or interleaved across all five events report installed and exit 0. Check mode preserves settings bytes and creates no backup.
2. Both seats run Checks 4 to 7. In each family independently, a missing SessionEnd group, duplicate PostToolUse, wrong Stop timeout, restricted SessionStart, extra managed PreToolUse, mixed group, modified command or marker in a third-party command must give exit 1 for all, identifying only the affected family as missing or stale. Claude also rejects swapped SessionStart groups, merged Stop groups and disabled asyncRewake. An absent file fails its family check without creation. Explicit install after interleaving restores canonical order with one byte-identical backup per family. Require the migration, waiter definition and upgrade tests and session-start smoke to pass.
3. The verifier runs `nl -ba scripts/lib/install-escalation-hook.py` and reviews the dispatch-base diff. Cite the event and family selection, full managed group comparison including relative order and the unchanged write path. Fail for a missing witness, command-only matching or check-time writes.

## Contract test

- **Test file:** `scripts/hook-group-order-contract-smoke.sh`
- **Assertions digest:** `sha256:3b9b06079424fa5efdaae921e665da50ebc46ccef3238aec8cfc00d42aea959c`
- **Oracle proof:** Host shell on `7e2ac418` with the new smoke. Checks 1 to 3 each exited 1 at the installed-status check after fresh settings passed. The installer reported missing or stale for each selected family after unrelated groups were added. Checks 4 to 7 exited 0, including 19 managed mutations, missing files, explicit installation, migration, both waiter tests and the session-start smoke.
- **Residual risk:** The installer seeds the fixture. Criterion 3 checks the definitions and write path independently.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately by the shared preparation meter.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, using stage 297 as a planning estimate. Initial attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the frozen digest and reviews `git diff <dispatch-base-sha>` against Path claims. Missing evidence, skipped Checks, changed oracle or edits outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable local fixtures only. No live controller, network, provider call or GUI required.
