# Stage card 239: Compare three global cost settings against the same completed batch

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/239-cost-tolerance-design
- **Proposal:** P-20261204-03c0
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

A 200,000-token preparation checkpoint required a separate decision after the run limits were lifted. The operator approved a design decision paper only.

## Objective

Compare three global cost settings against the same completed batch.

## Inputs

- `docs/reviews/review-20261206-batch-evidence.json`
- `skills/autometta-card-review/SKILL.md`
- `scripts/readiness-headroom.sh`
- `templates/phat-controller-mandate.yaml.tpl`
- `docs/tick-loop.md`
- `docs/dispatch-contract.md`

## Deliverables

Write `docs/reviews/global-cost-tolerance.md` with sections Control inventory, Three settings, Batch replay, Migration, Operator decision. Trace each control to its actual reader, precedence, scope, stop, reset/resume and operator action. Include preparation and cold reads, queue headroom, role/model spend, subscription reserves and pacing, drain expiry, token and clock caps, worker and verifier attempts, fix rounds and loop spend, timeouts and unattended cutoffs. Propose concrete Low, Medium and High settings. Preserve explicit manual metered top-up. Compare costs and interruptions for the same ordered batch using the supplied private evidence; make assumptions and unavailable quota history explicit. Describe existing-card and override migration, settings to retire and the decision still needed to implement it.

## Constraints

Work in the batch clone. Keep runtime settings, live subscriptions and the host installation intact. Private operational evidence belongs under the private review directory. The orchestrator owns the frozen test.

## Checks

- red: bash scripts/cost-tolerance-design-contract-smoke.sh

## Acceptance criteria

1. Worker and independent verifier run `bash scripts/cost-tolerance-design-contract-smoke.sh`. Baseline: exit 1 at the assertion below. Candidate: exit 0 with every case executed.
2. The verifier reads the deliverables and uses `git diff <dispatch-base-tip> HEAD` with the recorded immutable base. Check the following evidence and fail on a missing case, unsupported conclusion or an out-of-scope change. Sum the stage and role rows to recover 81,390,779 dispatch tokens across stages 224 to 234. Use the separately recorded 51,013,379 preparation tokens as an observation. Exclude the overlapping 83,877,378 attendance snapshot from the total. For each setting show the first binding stop, observed or modelled spend until then, estimated interruptions and continuation assumption; give a bounded range or unknown when observations cannot support an exact value. Show separately what each setting does about invalid configuration, actual provider exhaustion and paid fallback. Read each cited source and require a plausible migration and a worked example. Only the decision paper is worker-owned.

## Contract test

- **Test file:** `scripts/cost-tolerance-design-contract-smoke.sh`
- **Assertions digest:** `sha256:8fd85cb748af54880a1739482d1d39872ce6a259061313bc1bed01225ea0db49`
- **Oracle proof:** On batch baseline `0f65cfe`, exit 1: missing review report. The independent verifier judges the substance as specified in criterion 2.

## Out of scope

Publishing, deploying the result to other repos and changing spend, authority or retention policy.

## Budget

- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens, rounded from the batch clone worker and verifier medians of 2.42M and 1.84M. Preparation checkpoint 10 percent. Existing quota and budget gates apply.

## Dispatch envelope

Record observed outputs and evidence for each criterion. The independent verifier owns the verdict.
