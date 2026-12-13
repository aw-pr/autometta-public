# Stage card 290: Separate quota refusals from numbered source and content errors

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/290-provider-error-classification
- **Proposal:** P-20261213-ebd6
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Both seats use subscription. Sol handles the bounded shell change and Opus independently checks the failure path and evidence.
- **Open decisions:** none
- **Cold read:** Pending independent Claude review by the operator before admission.
- **Path claims:** scripts/usage-limit.sh, scripts/tick.sh

## Surfacing concern

Two missing verifier verdicts caused hour-long pauses. The log printed Python RATE_LIMIT lines before a provider content refusal.

## Objective

Use the provider record for quota decisions and surface a terminal verifier content refusal on the first missing verdict.

## Inputs (read these in your own context)

- `scripts/usage-limit.sh` and `scripts/tick.sh`, shared detector, refusal handler and dead verifier path.
- `scripts/escalations.sh`, stalled stage scan.
- `scripts/pause-accounting-contract-smoke.sh`, finished-role fixture.

## Deliverables

1. `scripts/usage-limit.sh` must distinguish the listed provider records from numbered source and retain completion suppression.
2. `scripts/tick.sh` must settle the content refusal separately with a distinct tick diagnostic and existing stalled escalation.

## Constraints

Claims review found the worker, verifier and pause handler share usage_limit_hit. The dashboard scanner has its own banner rule. Leave it, the reset policy and rewind limits alone. The older keeps-work smoke deliberately expects a rewind for unnumbered session-limit prose. Preserve that case. This change covers numbered excerpts and the explicit terminal refusal below. Ordinary invalid requests need only miss quota detection.

## Checks

- red: bash scripts/provider-error-classification-contract-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh

## Acceptance criteria

1. Both seats use Check 1. Numbered Python RATE_LIMIT and rate_limit lines alone or followed by an invalid request, and a content error alone, give exit 1 and no hit. A real Claude session banner, Codex usage banner or HTTP 429 error returns the actual line unless completed. A 429 after source returns that 429.
2. Both seats use Check 1. For a dead verifier without a verdict, numbered source followed by the cybersecurity content flag leaves quota unpaused, clears the PID and current stage, retains attempt one and the candidate file in its run tree, and raises the stalled escalation without redispatch. Log content refusal, content policy or provider refusal explicitly in the tick trace.
3. Both seats run Checks 2 and 3 for reset selection and bounded preservation of interrupted work.

## Contract test

- **Test file:** `scripts/provider-error-classification-contract-smoke.sh`
- **Assertions digest:** `sha256:aa26230981bb1db051290d22911703e9793a14717c3097cdedf539208f604d31`
- **Oracle proof:** On `48620fce` the red Check exited 1. The real tick paused quota on numbered source followed by the content flag. The standalone banner, completion and content controls passed. A separate mixed probe returned line 48 instead of the 429.
- **Residual risk:** Dropping the first match alone can hide a genuine later refusal. The mixed fixture checks its exact text.
- **Preparation receipt:** Harness class. Host Bash in the isolated planning worktree on `48620fce`. Both green Checks exited 0, one PASS each. The scoped rehearsal excludes unrelated contracts. The historical suite in `docs/reviews/2026-12-11-wave-2-baseline.md` predates this base. Full batch regression, independent review and admission replay remain with the operator.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and outcome. Colours describe the base. All must exit zero on the candidate. The independent verifier checks the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff against Path claims. Missing evidence, a skip, altered oracle or out-of-scope edit fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use Bash, Git, Python 3, jq and yq with disposable offline fixtures. No network, GUI, live controller or provider calls.
