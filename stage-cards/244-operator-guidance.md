# Stage card 244: Clarify referee authority, recovery log syntax and the release decision

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/244-operator-guidance
- **Proposal:** P-20261206-39be, P-20261204-5a16, P-20261206-b845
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

In one run a proven correction was applied under park. Another repair was refused twice after adding text below an existing heading. A version announced in the README preceded its actual release by four days.

## Objective

Clarify referee authority, recovery log syntax and the release decision.

## Inputs

- `docs/dispatch-contract.md`
- `scripts/lib/referee.py`
- `scripts/lib/reassessment.py`
- `docs/PUBLISH-WORKFLOW.md`
- `skills/autometta-escalations/SKILL.md`
- `stage-cards/202-referee.md`

## Deliverables

Edit only the three documentation surfaces in the frozen test. In the dispatch contract explain park for an amend ruling versus correct/tighten under four proofs, recording applied changes. In the escalation skill include a literal append-at-EOF example with the required blank line and fresh `## Recovery log` heading even if a previous section exists. Distinguish the permitted recovery fields and oracle-route digest from unrelated card changes including Budget. Add the conditional post-merge decision to the publish checklist, covering verification of both tag and release for a versioned PR and no release owed for an ordinary PR.

## Constraints

Work in the batch clone. Keep runtime settings, live subscriptions and the host installation intact. Private operational evidence belongs under the private review directory. The orchestrator owns the frozen test.

## Checks

- red: bash scripts/operator-guidance-contract-smoke.sh

## Acceptance criteria

1. Worker and independent verifier run `bash scripts/operator-guidance-contract-smoke.sh`. Baseline: exit 1 at the assertion below. Candidate: exit 0 with every case executed.
2. The verifier reads the deliverables and uses `git diff <dispatch-base-tip> HEAD` with the recorded immutable base. Check the following evidence and fail on a missing case, unsupported conclusion or an out-of-scope change. Compare the authority description to the ruling branches in referee.py and the approved stage 202 contract. Compare a worked valid repair append and the existing-section-only counterexample to the exact appendix predicate in reassessment.py. Walk both a versioned merge and an ordinary merge through the documented checklist. Check placement at the point where each operator takes the action. Check only these three Markdown files changed.

## Contract test

- **Test file:** `scripts/operator-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:09dfca73ff6144c93f6b93737f6dde4705b89b53ee43c399b365495fede26724`
- **Oracle proof:** On batch baseline `0f65cfe`, exit 1: recovery guidance lacks. The independent verifier judges the substance as specified in criterion 2.

## Out of scope

Publishing, deploying the result to other repos and changing spend, authority or retention policy.

## Budget

- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens, rounded from the batch clone worker and verifier medians of 2.42M and 1.84M. Preparation checkpoint 10 percent. Existing quota and budget gates apply.

## Dispatch envelope

Record observed outputs and evidence for each criterion. The independent verifier owns the verdict.
