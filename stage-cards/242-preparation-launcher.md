# Stage card 242: Identify the launcher revision and start preparation through the configured checkout

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/242-preparation-launcher
- **Proposal:** P-20261203-67f7, P-20261206-b9cb
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, 6 December. No blocking findings. The verifier judges the substantive evidence in criterion 2.
- **Pairing rationale:** Codex works the defined cases on subscription. Claude independently checks the evidence and scope before landing. Both seats use the CLI.

## Surfacing concern

The installed launcher could identify the checkout SHA while rejecting its prep-start verb. Startup guidance needs to work even with that earlier launcher.

## Objective

Identify the launcher revision and start preparation through the configured checkout.

## Inputs

- `bin/autometta`
- `scripts/resolve-root.sh`
- `skills/autometta-card-review/SKILL.md`
- `scripts/lib/prep-meter.py`

## Deliverables

Extend version output with a separate line `launcher: <revision>` (additional description permitted) using the physical launcher tree, including installed VERSION and unknown fallback. Preserve every existing root/version line. Use the resolver shipped next to the launcher, including its checkout versus VERSION precedence. Give card-review a portable procedure that resolves the checkout from the configured scripts root before invoking its bin/autometta for prep-start and prep-stop from the target repository. Use it on a machine with a stale PATH launcher. Do not require reinstalling or modifying the host.

## Constraints

Work in the batch clone. Keep runtime settings, live subscriptions and the host installation intact. Private operational evidence belongs under the private review directory. The orchestrator owns the frozen test.

## Checks

- red: bash scripts/preparation-launcher-contract-smoke.sh

## Acceptance criteria

1. Worker and independent verifier run `bash scripts/preparation-launcher-contract-smoke.sh`. Baseline: exit 1 at the assertion below. Candidate: exit 0 with every case executed.
2. The verifier reads the deliverables and uses `git diff <dispatch-base-tip> HEAD` with the recorded immutable base. Check the following evidence and fail on a missing case, unsupported conclusion or an out-of-scope change. Replay the two-root and missing-VERSION cases in the frozen test. Exercise the documented start/stop through the checkout from a disposable Git subscriber with an intentionally stale command first on PATH, a fresh controller home and no live agents. Show the meter was created for the subscriber then removed. Check the existing version consumers and check that the skill starts accounting before authoring. Worker-owned files are bin/autometta, the card-review skill and, if needed, the existing root resolver.

## Contract test

- **Test file:** `scripts/preparation-launcher-contract-smoke.sh`
- **Assertions digest:** `sha256:35135e0870ff8f9a5f0efe3046bbdadf3bec3671b557265d1122dddad2fc5e86`
- **Oracle proof:** On batch baseline `0f65cfe`, exit 1: launcher revision is missing. The independent verifier judges the substance as specified in criterion 2.

## Out of scope

Publishing, deploying the result to other repos and changing spend, authority or retention policy.

## Budget

- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens, rounded from the batch clone worker and verifier medians of 2.42M and 1.84M. Preparation checkpoint 10 percent. Existing quota and budget gates apply.

## Dispatch envelope

Record observed outputs and evidence for each criterion. The independent verifier owns the verdict.
