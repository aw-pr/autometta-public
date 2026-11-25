# Stage card 185: Run the same cheap card checks at review and queue insertion

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/185-shared-card-preflight
- **Proposal:** P-20261125-f01a
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 2
- **Dispatch:** serial
- **Depends on:** 184-preparation-receipts
- **Pairing rationale:** Sonnet implements the shared validation. Sol verifies the historical contradictions and legacy admissions.
- **Open decisions:** none
- **Cold read:** Claude Sonnet reviewed the four cards and frozen fixtures together. Its material findings are incorporated in the criteria. Review used 48,965 cache-inclusive tokens.

## Surfacing concern

Strict lint accepted the original Promo Flow 71 screenshot instruction and the mixed Gate and Depends on fixture. Queue insertion refused the latter. A second full rehearsal missed both.

## Objective

Make a bounded worker attempt the default once the inexpensive admission checks pass.

## Inputs

- `scripts/card-lint.sh`
- `scripts/add-stage.sh`
- `templates/stage-card.md`
- `templates/verifier-prompt.md`
- `skills/autometta-card-review/SKILL.md`
- `skills/autometta-oracle/SKILL.md`
- `skills/autometta-run-design/SKILL.md`

## Deliverables

1. Share the deterministic rules between card lint and insertion. Reject conflicting dependency metadata, absent explicitly named existing regression scripts, a stale named assertion digest and an explicit instruction for the verifier to persist screenshots outside its report. Allow the worker to save evidence and the verifier to inspect it. Limit path matching to concrete command inputs. Treat an exact path in this card’s numbered Deliverables or a named prerequisite’s numbered Deliverables as declared new. Handle those files according to when they become available.
2. Preserve the lightweight legacy fixture and no-oracle card formats supported at admission. Keep the existing full authoring lint for full cards, plus static preflight checks. Apply relevant shared checks before queue mutation. Retain idempotent admission and a useful diagnosis. Advisory findings such as a symbol named in prose should stay advisory.
3. Align the three skills and card template. Default to the core red-on-base oracle, seat and evidence ownership, cheap claims and input checks, boundaries and headroom. Cold reads may be pooled or omitted for routine work, with the reason recorded. Require a named risk for a reference build or repeated whole-suite baseline. Reuse evidence from unchanged inputs, command, environment and seat. At the existing 10% or 15-minute checkpoint choose dispatch, reduce scope or justify specific extra proof. Cross-family verification on the candidate remains mandatory for this workflow.

## Acceptance criteria

1. Both seats run the frozen shared preflight smoke and `bash scripts/card-lint-smoke.sh`. The same bad card fails each normal entry point with the specific same rule, and the valid worker-saves/verifier-inspects card is admitted. Refusal preserves the queue bytes.
2. The verifier also probes a stale well-formed digest, an input promised by a queued prerequisite, duplicate admission and a legacy minimal card. The insertion boundary verifies the named frozen bytes without executing acceptance commands. Queue prerequisites wait for landed evidence as before.
3. The verifier checks the three skills and stage-card template agree on the light default, conditional extra checks, reuse and independent acceptance. Run `bash scripts/dependency-graph-smoke.sh dispatch` to prove compatibility.

Both seats run `bash scripts/shared-preflight-contract-smoke.sh` from the candidate checkout. The verifier records commands and observations for every criterion. Use disposable fixtures. The initial frozen positive path is intentionally left to the worker and independent verifier.

The baseline graph regression passed all 15 tests using the existing JupyterLab interpreter with jsonschema. In a seat where the default Python lacks that package, use `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh` or an equivalent local interpreter. No dependency installation is required on this host.

## Constraints

Keep the frozen block intact. Preserve historical cards, role boundaries, subscription routes and existing caps. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/shared-preflight-contract-smoke.sh`
- **Assertions digest:** `sha256:e81ab41e821802e49e38c5dfd397d8d764b7b60348bd12ea5c1ad1995a7c0ebd`
- **Oracle proof:** On 32df27e the good control lints and queues. Strict lint then accepts mixed Gate and Depends on. The original screenshot direction was separately reproduced. Full positive replay is owed by both seats.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier. Four first attempts total 12M, with 12M pooled for diagnosed retries. Recent harness pairs typically used around 2.5M. Track preparation and attendance separately.

## Dispatch envelope

Worker writes `state/envelopes/185-shared-card-preflight.json`. Verifier writes `state/verifiers/185-shared-card-preflight.json`.

## Recovery log

Attempt 1 started at 20:46:49 UTC on 25 November 2026 from `862e4a41`. The worker reported PASS. The independent verifier failed C1, C2 and C3. The tick preserved the six changed files at `wip/185-shared-card-preflight-attempt-1`, commit `dcffd5df7381956b1f03d658fb46758feca638cf`. The verified archive at `state/uat/185-shared-card-preflight/attempt-1/` contains the card, frozen test, worker envelope, verifier report and both logs. The worker used 1,175,824 and the verifier 873,836 cache-inclusive tokens. Attempt 2 has the same acceptance criteria, digest and pairing. Its re-brief is the commit introducing this entry.

## Re-brief for attempt 2

Start by restoring only the six implementation and guidance files from the preserved commit into the fresh worktree. Obtain their exact names with `git diff-tree --no-commit-id --name-only -r dcffd5df`. Keep this card and every frozen block from the dispatch base. The archived verifier report contains the independent observations for all three criteria.

1. Check the entire historical C11 criterion from Promo Flow 71 at `8460e893`: the verifier opens the page, then “It saves screenshots under” the stage UAT directory. Compare that with “The verifier inspects the evidence after the worker saves screenshots”. Determine who performs the write across clauses and within the criterion. Preserve worker-owned writes, independent visual inspection and verifier report writes. Keep this distinction in ordinary regression tests.
2. Parse exact backticked file paths in numbered deliverables, including prose such as “Create” before the path. Cover both the current card and its named queued prerequisite. The consumer may queue ahead of the landing. A missing, explicitly existing regression script still requires a diagnostic even if its basename contains the card ID. Honour the narrow legacy no-oracle convention covered by the card-lint smoke. A general card-ID substring exemption is too broad.
3. Reuse the full static named-contract validator in strict lint and at insertion, including presence, valid markers, card ownership and the computed digest. Apply the same specific finding before queue mutation. Retain no-oracle compatibility and idempotence. Inspect files as data. Acceptance commands execute only in their assigned seats.
4. Audit the frontmatter descriptions, main instructions, completion checklists and template together. Align how they describe conditional cold reads, full reference builds, baseline reuse and the 10% or 15-minute checkpoint. Report the reason for any extra preparation. The independent verifier still checks the candidate.
5. Replay every failed observation from the archived report at both public entry points using disposable fixtures. Check the two existing passing smokes and the dependency graph regression using the interpreter named above. The independent verifier checks all three criteria again before landing.
