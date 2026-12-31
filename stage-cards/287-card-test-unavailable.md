# Stage card 287: Distinguish an unavailable Check from a failed Check

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/287-card-test-unavailable
- **Proposal:** P-20261210-652f, P-20261210-5be3
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol worker at high effort for the scoped change and Opus CLI verifier for independent contract and evidence review. The serial subscription run keeps the pairing used for stages 262 to 279.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Checked that the fixture itself passes lint. Defined absence and evidence requirements for both seats.
- **Path claims:** scripts/card-test.sh, skills/autometta-card-review/SKILL.md

## Surfacing concern

Replay omits local interpreter environments. A declared Check can fail to start, while an actual shell assertion can also return 127. Treating those as equivalent hides either the environment gap or a genuine regression.

## Objective

Report declared missing executables as replay gaps and have the preparation guidance take its baseline from the replay environment.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, direct and sandbox Check runner and receipt writer.
- `scripts/add-stage.sh`, strict receipt freshness consumer.
- `skills/autometta-card-review/SKILL.md`, baseline procedure.
- `memory/proposals.jsonl`, P-20261210-652f and P-20261210-5be3.

## Deliverables

1. `scripts/card-test.sh`: With a matching Seat gap, classify a provably absent top-level Check executable as GAP in each replay seat. Retain a failing outcome for unavailable undeclared commands and actual failing checks.
2. `skills/autometta-card-review/SKILL.md`: Take Check labels from isolated card-test replay with its controller environment, before cold read. Recheck from the final committed base before admission.

## Constraints

No copying .venv, environment bypass or receipt consumer change. Keep exact base-commit, card and oracle freshness checks, including changed prerequisites. GAP is a preparation mismatch requiring disposition. Preserve the existing advisory receipt treatment of declared gaps. A shell expression or existing executable returning 126/127 alone is insufficient evidence of an absent top-level command. Preserve existing dependency-aware red/green labels and receipt provenance.

Classify a missing direct executable path such as .venv/bin/python in both host and sandbox replays only with the corresponding declaration and demonstrated absence. Exclude shell wrappers and commands merely returning 126 or 127. Review of a GAP is an author responsibility in the skill. Keep exact HEAD freshness. The dependency commit changes a file that a declared Check uses. Verify the updated skill in the diff.

## Checks

- red: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-baseline-guidance-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. The real replay receipt distinguishes the declared absent interpreter (GAP) from undeclared absence, numeric exit 127 from an available command, and an actual failed assertion (FAIL). Real green and red controls pass and the receipt identifies the replay base.
2. Independently prove the receipt consumer still warns after a dependency commit using a temporary subscriber, then obtains a fresh receipt after a successful replay. Check that a declared GAP remains explicit in the receipt and requires preparation review even where the advisory consumer accepts it. Record the card-test and add-stage commands, receipts, revision and warnings. Check the skill points authors to the actual replay environment before cold read. Missing evidence fails.

## Contract test

- **Test file:** `scripts/card-test-unavailable-contract-smoke.sh`
- **Assertions digest:** `sha256:0c851882c0059eb9043cbd10f8cf4783f086374cbadf8006ed7b4fe04d5168a7`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. Replay reached the missing interpreter and recorded FAIL with exit 127 instead of GAP for check 1. A disposable classification stand-in passed the full matrix on retry using a fixture launcher. One earlier control and two selected regression smokes hit intermittent process-group cleanup EPERM separately from the intended red.
- **Residual risk:** The fixture launcher marks process entry but does not prove a real Codex sandbox seat. Sandbox replay and independent receipt checks remain required.
- **Preparation receipt:** All 3 labelled green Checks passed on `5f6e226` with isolated fixtures. The two replay regressions passed on retry after intermittent cleanup errors. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/card-test.sh, skills/autometta-card-review/SKILL.md. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.

## Recovery log

- Fixer round 1, dispatched 2026-12-12T01:04:15Z on base 2ce8d42bc7de97f064083be40762c6d1936a8420. Fixed from a9c242bbcd6e0741ee97a29f4b992b0907de835a (wip/287-card-test-unavailable-attempt-1) in 73276f0e674c8757b0a2f9dbb0c9f3a11b8f6657. Ordinary Codex sandbox Check mismatches with an explicit Seat gap lost advisory GAP treatment when the missing-executable classification was introduced. Restored the sandbox GAP branch after the PASS and exit 126/127 guards. The card-test CLI delegates to this runner, and add-stage consumes its receipts.. Evidence in state/uat/287-card-test-unavailable/fix/1/evidence.md.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/card-test-unavailable-contract-smoke.sh` these expectations move:

- The `rows` helper, for a green that passes: `check-N` and `sandbox-check-N` both PASS; now `sandbox-check-N` PASS and no `check-N` row. GAP, FAIL and red rows still need both.

The assertions digest moves from `sha256:9ff75c56fb175585bbc0b2bc4764cd8208cbb8a0a7a97d18fa965451a27e6da0` to `sha256:0c851882c0059eb9043cbd10f8cf4783f086374cbadf8006ed7b4fe04d5168a7`.
