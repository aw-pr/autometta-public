# Stage card 222: Test the card before dispatch

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/222-card-test
- **Proposal:** P-20261130-1972
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Path claims:** scripts/card-test.sh, bin/autometta, scripts/card-lint.sh, templates/stage-card.md, scripts/add-stage.sh, skills/autometta-card-review/SKILL.md, skills/autometta-oracle/SKILL.md, skills/autometta-run-design/SKILL.md, docs/dispatch-contract.md, docs/runbook.md, templates/orchestrator-checklist.md, scripts/card-test-contract-smoke.sh
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. The timeout fixture now checks that the foreground shell and its sleeping child have both exited.

## Surfacing concern

On 30 November the operator said the prechecks “cost a lot and dont give much”. Card 206's preparation subagents used about 86.7M cache-inclusive tokens against a 20M attempt estimate. Earlier prose parsers also got the answer wrong. Stage 185 exhausted three attempts and 6,484,708 tokens. Stage 191 still misread duplicate metadata and fenced examples on attempt three. See their final re-briefs and `memory/feedback-card-preparation-cost.md`.

The operator approved P-20261130-1972 on 1 December (“Yes approve those and the policy ones”), added “I think we should also test the card itself card issues are a major source of failure.” and selected “Advisory only” for queueing. Card 223 owns spend visibility. Claude Opus 5.5 and its drafting session supplied the earlier test and design. Astra completed the card and isolated the fixture environment.

## Objective

Give the preparer a reproducible answer to whether a card's declared checks behave as expected on the dispatch base and in the seat that will judge them.

Definitions this card fixes:

- A check is one unindented `- red: COMMAND` or `- green: COMMAND` line under one top-level `## Checks` heading. Ignore blank lines. The command is literal shell text. Reject prose, fences, a command wrapped in backticks, an empty command and duplicate sections. An absent or empty section earns a NOTE. Existing cards remain usable.
- The base is the target repository's HEAD. Require the card at the same path and with the same bytes at HEAD. A dirty unrelated file never enters a replay. Each command runs in a disposable local clone at that SHA with its own temporary Autometta and controller home. Use separate clones for separate commands. Remove them afterwards.
- Green means exit zero. Red means an executed check failed. Failure to start the command or sandbox, and a timeout, cannot prove an expected red. Bound each check to 600 seconds by default. A sandbox that cannot start earns a WARN and host checks still run.
- A receipt is fresh when both the SHA-256 of the current card bytes and the current HEAD match it. A WARN alone leaves a receipt usable. Receipt state is local to the target repo.

## Inputs (read these in your own context)

- `scripts/card-lint.sh` (`sections_from`, `lint_card`, `contract_test_finding`)
- `scripts/check-contract-test-gate.sh` (`cmd_verify_card`)
- `scripts/models.sh` (`agent_family_for_identity`)
- `scripts/add-stage.sh` (`extract_stage_id`, `main`)
- `bin/autometta`, `templates/stage-card.md`, `templates/orchestrator-checklist.md`
- `scripts/card-test-contract-smoke.sh`, `skills/autometta-card-review/SKILL.md`, `skills/autometta-oracle/SKILL.md`, `skills/autometta-run-design/SKILL.md`

## Deliverables

1. `scripts/card-test.sh` accepts REPO CARD and optional `--timeout SECS` (positive integer). Validate the target Git repo and in-repo card with a valid stage id. Usage errors exit 2 without a receipt. An uncommitted card yields a single FAIL card result. Otherwise run strict lint, the named contract gate, the declared frozen test (expected red, WARN if none), and each declared check in order. Reuse the existing family resolver. When either seat is Codex, repeat the Checks commands under the CLI workspace sandbox using its command-running interface. Honour `AUTOMETTA_CODEX_BIN` for the fixture. For exact Inputs rows consisting of a backticked path followed by parenthesised, comma-separated backticked identifiers, warn about each missing symbol or file. Leave prose alone. Keep existing lint failures visible independently. Continue collecting independent results after a mismatch.
2. `bin/autometta` exposes the script as `autometta card-test REPO CARD [--timeout SECS]` and lists the verb in usage.
3. `scripts/card-lint.sh` validates the Checks format. A malformed section produces one checks finding per bad fixture, a WARN by default or ERROR under strict lint. Keep the earlier lint contract.
4. `templates/stage-card.md` includes one Checks section with both red and green examples. Place explanatory prose outside the section.
5. `scripts/add-stage.sh` reads the receipt at insertion. An absent, unreadable, stale or failed receipt produces one stderr line starting `WARN card-test: ` naming the stage. A fresh receipt with no FAIL is quiet. Preserve previous admission, refusal and duplicate handling, including external cards and non-Git fixture repos.
6. `skills/autometta-card-review/SKILL.md`, `skills/autometta-oracle/SKILL.md` and `skills/autometta-run-design/SKILL.md` describe the cheap default: strict lint, one frozen case per criterion and testable constraint, base red and digest, filling in Checks and running card-test, and one independent cross-family cold read by default. Preserve authorised pairing exceptions. A larger test, reference implementation, code map or conventions survey needs a named risk on the card first.
7. `docs/dispatch-contract.md`, `docs/runbook.md` and `templates/orchestrator-checklist.md` document the same pre-queue workflow. Keep the Oracle proof checklist item.
8. `scripts/card-test-contract-smoke.sh` is the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass. The worker leaves the file unchanged.

## Constraints

Print one `PASS|FAIL|WARN <check> <reason>` line per result. Return 1 for one or more FAILs, otherwise 0 on a completed check. Write `state/card-tests/<stage-id>.json` with stage_id, repo-relative card, card_sha256, base_commit, checked_at (UTC) and ordered results with check, status and reason. Publish the receipt as one complete file. Keep replay writes away from the source checkout, its Git configuration and the caller's Autometta home. Never start an agent for a seat replay. Do not infer checks from free prose. This card uses the new command name reserved in the handover. Parked 191 owns card-check.

## Checks

- red: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh

## Acceptance criteria

1. Both seats run `bash scripts/card-test-contract-smoke.sh`, exit 0. The frozen cases cover lint precision, the template, CLI usage, successful and mismatching replays, frozen red and digest errors, checkout isolation, committed card identity, Codex replay and unavailability, Inputs symbols, queue compatibility, receipt warnings and the preparation guidance.
2. Both seats run the two green regression commands in Checks, each with fresh temporary Autometta and controller homes. Both exited 0 on 1 December 2026 at 9e5166a.
3. Verifier judgement, baseline inapplicable. Run the named cases and inspect the dispatch diff: (a) the mandatory work is limited to the cheap set and the prose states the named-risk rule; (b) receipt warnings cannot override an existing refusal or become a new gate; (c) the timeout covers the command and its descendants, the receipt is written atomically and a replay cannot be directed at the caller's checkout; (d) the changes are confined to Deliverables and new prose uses British English and repo-relative paths. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/card-test-contract-smoke.sh`
- **Assertions digest:** `sha256:60e87bfeaacfaeb2fb403bc4103d0bdf0713e20d0aa334c5c9dbc7fa56452088`
- **Oracle proof:** Offline scratch clone, workspace-write, dev 9e5166a. Full run exited 1. First output line begins “FAIL: 222-card-test: lint-checks-format: malformed line” for a fenced check accepted by base lint. All 14 cases ran individually. Only queue-unchanged passed (0). The other 13 exited 1 for the missing Checks, verb, receipt warning or guidance. The sandbox binary is a command-running fixture. No positive implementation or live sandbox replay was claimed.

## Out of scope

Preparation metering, repairing stages 185 or 191, replacing the canonical contract gate, an admission override, running a provider session and changing the actual dispatch sandbox.

## Budget

- **Worker wall-clock:** 65 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 7M cache-inclusive tokens estimated, 5M worker and 2M verifier, for command isolation, lint, receipt handling and two regression runs.

## Dispatch envelope

Worker writes `state/envelopes/222-card-test.json`. Verifier writes `state/verifiers/222-card-test.json`. Cite commands, outcomes and the closed judgement cases.

## Family-specific notes

Astra works at high effort and Sol verifies at high effort. Both use Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). Tests use fixture repos and temporary homes, need no GUI and make no assumption about a headless ancestor.

## Recovery log

Attempt 1 stopped before implementation. The timeout driver expected two PIDs but its declared fourth check invoked sleep directly. The orchestrator wired that check to the fixture and kept the timeout and PID requirements. The parent and child now also hold a shared file descriptor so the offline seat can detect a surviving descendant even when a process visibility probe returns no result. In disposable workspace-write controls, terminating the group passed and terminating only its parent failed. The full acceptance criteria and model pairing apply to attempt 2.
